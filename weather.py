#!/usr/bin/env python3
"""
Weather data fetcher script.
Supports multiple weather APIs: wttr.in (no API key) and OpenWeatherMap (requires API key).
"""

import sys
import json
import argparse
from urllib.request import urlopen, Request
from urllib.error import URLError, HTTPError
from urllib.parse import quote


def fetch_wttr_weather(location):
    """Fetch weather data from wttr.in API (no API key required)."""
    url = f"https://wttr.in/{quote(location)}?format=j1"

    try:
        request = Request(url, headers={'User-Agent': 'curl/7.68.0'})
        with urlopen(request, timeout=10) as response:
            data = json.loads(response.read().decode())
            return format_wttr_response(data, location)
    except (URLError, HTTPError) as e:
        return f"Error fetching weather data: {e}"
    except json.JSONDecodeError:
        return "Error parsing weather data"


def format_wttr_response(data, location):
    """Format wttr.in API response into readable text."""
    current = data['current_condition'][0]

    output = [
        f"\nWeather for {location}:",
        f"  Temperature: {current['temp_C']}°C / {current['temp_F']}°F",
        f"  Feels Like: {current['FeelsLikeC']}°C / {current['FeelsLikeF']}°F",
        f"  Condition: {current['weatherDesc'][0]['value']}",
        f"  Humidity: {current['humidity']}%",
        f"  Wind: {current['windspeedKmph']} km/h {current['winddir16Point']}",
        f"  Pressure: {current['pressure']} mb",
        f"  Visibility: {current['visibility']} km",
    ]

    return "\n".join(output)


def fetch_openweather(location, api_key):
    """Fetch weather data from OpenWeatherMap API (requires API key)."""
    url = f"https://api.openweathermap.org/data/2.5/weather?q={quote(location)}&appid={api_key}&units=metric"

    try:
        with urlopen(url, timeout=10) as response:
            data = json.loads(response.read().decode())
            return format_openweather_response(data)
    except HTTPError as e:
        if e.code == 401:
            return "Error: Invalid API key"
        elif e.code == 404:
            return f"Error: Location '{location}' not found"
        return f"Error fetching weather data: {e}"
    except URLError as e:
        return f"Error connecting to API: {e}"
    except json.JSONDecodeError:
        return "Error parsing weather data"


def format_openweather_response(data):
    """Format OpenWeatherMap API response into readable text."""
    output = [
        f"\nWeather for {data['name']}, {data['sys']['country']}:",
        f"  Temperature: {data['main']['temp']:.1f}°C",
        f"  Feels Like: {data['main']['feels_like']:.1f}°C",
        f"  Condition: {data['weather'][0]['description'].title()}",
        f"  Humidity: {data['main']['humidity']}%",
        f"  Wind: {data['wind']['speed']:.1f} m/s",
        f"  Pressure: {data['main']['pressure']} hPa",
        f"  Visibility: {data.get('visibility', 0) / 1000:.1f} km",
    ]

    return "\n".join(output)


def main():
    parser = argparse.ArgumentParser(
        description='Fetch weather data for a location',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  %(prog)s London
  %(prog)s "New York"
  %(prog)s Tokyo --api openweather --key YOUR_API_KEY
        """
    )
    parser.add_argument('location', help='City name or location')
    parser.add_argument('--api', choices=['wttr', 'openweather'], default='wttr',
                        help='Weather API to use (default: wttr)')
    parser.add_argument('--key', help='API key (required for OpenWeatherMap)')
    parser.add_argument('--json', action='store_true',
                        help='Output raw JSON response')

    args = parser.parse_args()

    if args.api == 'openweather':
        if not args.key:
            print("Error: --key is required when using OpenWeatherMap API")
            print("Get a free API key at: https://openweathermap.org/api")
            sys.exit(1)
        result = fetch_openweather(args.location, args.key)
    else:
        result = fetch_wttr_weather(args.location)

    print(result)


if __name__ == "__main__":
    main()
